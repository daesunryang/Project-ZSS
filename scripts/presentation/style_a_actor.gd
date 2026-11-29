class_name StyleAActor
extends Node3D
## A presentation-only actor. The mirror owns its metre-space position and yaw.

const MODEL_HEIGHT_M: float = 1.75
const MOVING_MIN_MPS: float = 0.09
const BLEND_SEC: float = 0.10
const MOVEMENT_HOLD_SEC: float = 0.46
const TELEPORT_MIN_MPS: float = 15.0
const IDLE: StringName = &"idle"
const WALK: StringName = &"walk"
const RUN: StringName = &"run"
const LIE: StringName = &"lie"
const PRONE: StringName = &"prone"
const SWING: StringName = &"swing"
const ATTACK: StringName = &"attack"

var _animation: AnimationPlayer
var _parts: Array[MeshInstance3D] = []
var _locomotion: StringName = IDLE
var _one_shot: StringName = &""
var _last_tick: int = -1
var _last_position: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _movement_left: float = 0.0
var _posture: StringName = &""


static func create(asset: String) -> StyleAActor:
	var scene: PackedScene = StyleAModels.actor_scene_for(asset)
	if scene == null:
		return null
	var actor: StyleAActor = StyleAActor.new()
	actor.name = "StyleAActor"
	var model: Node = scene.instantiate()
	actor.add_child(model)
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		actor.free()
		return null
	actor._animation = players[0] as AnimationPlayer
	var expected: Array = [IDLE, WALK, LIE, ATTACK] if asset == "zombie" else [IDLE, WALK, RUN, LIE, PRONE, SWING]
	for clip: StringName in expected:
		if not actor._animation.has_animation(clip):
			actor.free()
			return null
	for clip: StringName in [IDLE, WALK, RUN]:
		if actor._animation.has_animation(clip):
			actor._animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	actor.set_process(false)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if str(part.name).begins_with("hair_"):
			part.visible = part.name == &"hair_short"
		actor._parts.append(part)
	if actor._parts.is_empty():
		actor.free()
		return null
	actor._animation.animation_finished.connect(actor._on_animation_finished)
	# The GLB faces +Z. Gameplay yaw zero faces -Z.
	actor.rotation.y = PI
	return actor


## The snapshot tick advances for position updates. Duplicate mirror signals
## (e.g. item and posture changes) do not reset the measured movement.
func sync_pose(at: Vector3, yaw: float, tick: int, tick_rate: float, run_mps: float, posture: StringName = &"") -> void:
	if _last_tick < 0 or tick < _last_tick:
		_last_tick = tick
		_last_position = at
		_locomotion = IDLE
	elif at != _last_position:
		var offset: Vector3 = at - _last_position
		var elapsed: float = float(maxi(1, tick - _last_tick)) / tick_rate
		var speed: float = Vector2(offset.x, offset.z).length() / elapsed
		if speed > MOVING_MIN_MPS and speed < TELEPORT_MIN_MPS:
			_locomotion = RUN if speed >= run_mps and _animation.has_animation(RUN) else WALK
			_movement_left = MOVEMENT_HOLD_SEC
			set_process(true)
		_last_tick = tick
		_last_position = at
	_yaw = yaw
	_posture = posture
	if posture != &"":
		_one_shot = &""
		rotation.y = _yaw + PI
		_play(posture)
	elif _one_shot == &"":
		rotation.y = _yaw + PI
		_play(_locomotion)


func _process(delta: float) -> void:
	_movement_left -= delta
	if _movement_left <= 0.0:
		set_process(false)
		_locomotion = IDLE
		if _posture == &"" and _one_shot == &"":
			_play(IDLE)


func play_attack(clip: StringName, yaw: float) -> void:
	if _posture != &"" or not _animation.has_animation(clip):
		return
	_one_shot = clip
	rotation.y = yaw + PI
	if _animation.current_animation == clip:
		_animation.seek(0.0, true)
	else:
		_play(clip)


func _on_animation_finished(clip: StringName) -> void:
	if clip == _one_shot:
		_one_shot = &""
		rotation.y = _yaw + PI
		_play(_locomotion)


func _play(clip: StringName) -> void:
	if _animation.assigned_animation == clip:
		return
	# The imported poses are one frame long. Apply the full pose before it stops.
	if clip == LIE or clip == PRONE:
		_animation.play(clip, 0.0)
		_animation.advance(0.0)
	else:
		_animation.play(clip, BLEND_SEC)


# Release the instance-specific overrides while every mesh is still alive.
# The headless renderer can otherwise query a freed material during teardown.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	for part: MeshInstance3D in _parts:
		if not is_instance_valid(part):
			continue
		for surface: int in range(part.mesh.get_surface_count()):
			var override: Material = part.get_surface_override_material(surface)
			if override != null:
				part.set_surface_override_material(surface, null)


## Appearance changes infrequently. Instance-only overrides preserve shared GLBs.
func apply_appearance(catalog: AppearanceCatalog, selection: Dictionary, height_m: float, alpha: float = 1.0, dead: bool = false) -> void:
	var build: AppearanceOption = _option(catalog, selection, "body_type")
	var height: AppearanceOption = _option(catalog, selection, "height")
	var hair: AppearanceOption = _option(catalog, selection, "hair_style")
	var width: float = build.scale if build != null else 1.0
	scale = Vector3(width, height_m * (height.scale if height != null else 1.0) / MODEL_HEIGHT_M, width)
	var hairstyle: String = hair.option_id if hair != null else "short"
	var colors: Dictionary[String, Color] = {}
	for slot_id: String in ["skin_tone", "hair_color", "top_color", "bottom_color"]:
		var option: AppearanceOption = _option(catalog, selection, slot_id)
		if option != null:
			colors[slot_id] = option.color
	for part: MeshInstance3D in _parts:
		if str(part.name).begins_with("hair_"):
			part.visible = str(part.name) == "hair_" + hairstyle
		for surface: int in range(part.mesh.get_surface_count()):
			var source: StandardMaterial3D = part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var tint: Color = _tint(source, colors)
			if dead:
				tint = tint.darkened(0.35)
			tint.a *= alpha
			if tint.is_equal_approx(source.albedo_color):
				part.set_surface_override_material(surface, null)
				continue
			var material: StandardMaterial3D = source.duplicate() as StandardMaterial3D
			material.albedo_color = tint
			if tint.a < 1.0:
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			part.set_surface_override_material(surface, material)


static func _option(catalog: AppearanceCatalog, selection: Dictionary, slot_id: String) -> AppearanceOption:
	var slot: AppearanceSlot = catalog.get_slot(slot_id)
	if slot == null:
		return null
	var chosen: AppearanceOption = slot.get_option(str(selection.get(slot_id, "")))
	return chosen if chosen != null else slot.get_option(slot.default_option_id)


static func _tint(source: StandardMaterial3D, colors: Dictionary[String, Color]) -> Color:
	match source.resource_name:
		"skin", "skin_light":
			return colors.get("skin_tone", source.albedo_color).lightened(0.08 if source.resource_name == "skin_light" and colors.has("skin_tone") else 0.0)
		"jacket", "jacket_light":
			return colors.get("top_color", source.albedo_color).lightened(0.13 if source.resource_name == "jacket_light" and colors.has("top_color") else 0.0)
		"pants":
			return colors.get("bottom_color", source.albedo_color)
		"hair":
			return colors.get("hair_color", source.albedo_color)
	return source.albedo_color
