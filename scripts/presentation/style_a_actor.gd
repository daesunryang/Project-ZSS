class_name StyleAActor
extends Node3D
## A presentation-only actor. The mirror owns its metre-space position and yaw.

## It leaves the standing pose for one laid over the clip (BodyPose), or is back.
signal pose_changed()
## `count` empty cases leave the gun at `at` (world), `way` m/s in its space.
signal cases_out(at: Transform3D, way: Vector3, count: int)
## The hands make a sound (GunSounds) with the gun at `at` (world).
signal gun_handled(sound: String, at: Vector3)

const MODEL_HEIGHT_M: float = 1.75
const LOD_PREFIX: String = "lod_"
# A shared bound lets all outfit parts switch at one distance and encloses floor poses.
const LOD_BOUNDS := AABB(Vector3(-1.25, -0.50, -2.0), Vector3(2.50, 2.75, 4.0))
const MOVING_MIN_MPS: float = 0.09
const BLEND_SEC: float = 0.10
const LIE_BLEND_ROOM: float = 1.5
const MOVEMENT_HOLD_SEC: float = 0.46
const TELEPORT_MIN_MPS: float = 15.0
const IDLE: StringName = &"idle"
const WALK: StringName = &"walk"
const RUN: StringName = &"run"
const LIE: StringName = &"lie"
## In a bed: the breathing idle on its back. The soles are this far from the
## middle of the mattress (the bed's head end is its -Z side).
const SLEEP: StringName = &"sleep"
const SLEEP_SOLES_M: Vector3 = Vector3(0.0, 0.13, 0.86)
const PRONE: StringName = &"prone"
const SWING: StringName = &"swing"
const ATTACK: StringName = &"attack"
# Optional clips. Only the motion-capture pilot models carry them.
const DIE: StringName = &"die"
const BITE: StringName = &"bite"
const HIT: StringName = &"hit"
const CRAWL: StringName = &"crawl"
const RISE: StringName = &"rise"
## Killed before this share of the rise clip, a zombie is still near the
## ground: it sinks back onto its back instead of standing up to fall.
## PROVISIONAL (docs/15 ZR-05).
const RISE_LOW_SHARE: float = 0.5
## How long the colours come back after the rise began, for a model without
## the rise clip: the length of that clip (docs/15 ZR-08).
const RISE_SHADE_SEC: float = 3.1
## What the colours of a dead body are multiplied by.
const DEAD_SHADE: Color = Color(1.0 - ModularPersonLook.DEAD_DARKEN, 1.0 - ModularPersonLook.DEAD_DARKEN, 1.0 - ModularPersonLook.DEAD_DARKEN)
const PACE_MIN: float = 0.6
const PACE_MAX: float = 1.8
const ZOMBIE_VARIANTS: PackedStringArray = ["workwear", "suit", "patient", "police", "firefighter", "student", "delivery"]
## Catalog ids whose closest Style A part has a different name (both LODs).
const HAIR_PARTS: Dictionary[String, String] = {"crop": "short", "parted": "medium", "afro": "curly"}
const HAT_HAIR: PackedStringArray = ["short", "buzz", "crop"]
const PRONE_FEET_SHAPE: StringName = &"prone_feet"
const RIGHT_HAND_BONE: String = "b_hand_r"
const GRIP_DIRECTION: Vector3 = Vector3(0.0, 0.26, 1.0)
const GRIP_INSET_M: float = 0.085
const WEAPON_ATTACHMENT_NAME: String = "RightHandAttachment"
const WEAPON_MODEL_NAME: String = "HeldWeapon"
const FIREARM_ATTACHMENT_NAME: String = "RightHandFirearm"
const FIREARM_MODEL_NAME: String = "HeldFirearm"
## The stand-in for a gun whose model does not exist yet (F-17): a box that
## follows the rule of the models, grip at the origin and muzzle along -Z.
const FIREARM_BOX_SIZE: Vector3 = Vector3(0.05, 0.12, 0.45)
const FIREARM_BOX_GRIP_FROM_REAR_M: float = 0.1
const REPRESENTATIVES: Dictionary[String, String] = {
	"dev_melee_pipe": "item_pipe", "melee_baton": "item_pipe",
	"melee_stun_baton": "item_pipe", "melee_crowbar": "item_pipe",
	"melee_wrench": "item_pipe", "melee_spear": "item_pipe",
	"melee_chainsaw": "item_blade", "melee_hunting_knife": "item_blade",
	"melee_kitchen_knife": "item_blade", "melee_katana": "item_blade",
	"melee_machete": "item_blade", "melee_sickle": "item_blade",
	"melee_fire_axe": "item_axe", "melee_hatchet": "item_axe",
	"melee_hammer": "item_axe", "melee_pickaxe": "item_axe",
	"melee_shovel": "item_axe", "melee_sledgehammer": "item_axe",
	"melee_wooden_bat": "item_bat", "melee_metal_bat": "item_bat",
	"melee_nail_bat": "item_bat", "melee_barbed_wire_bat": "item_bat",
}
## A cooking tool is made to stand on the ground. In the hand the end of the
## pan's handle is at the origin, the handle runs up +Y and the bottom faces -X,
## the side that leads in the swing. The pot is held by its right ear, where a
## hand closes round a handle, with the lid on the side of the palm.
const HELD_POSES: Dictionary[String, Transform3D] = {
	"frying_pan": Transform3D(Basis(Vector3.BACK, -0.083) * Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN), Vector3(-0.0509, 0.2372, 0.0)),
	"cooking_pot": Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(-0.1245, 0.087, -0.1005)),
}
## Every other weapon model looks along +X (the edge, the claw, the hook), so the
## hand holds it turned half round its handle.
const FRONT_FIRST: Transform3D = Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3.ZERO)
# Legacy floor models point along +X and have an elevated handle.
const FLOOR_GRIP_HEIGHT_M: Dictionary[String, float] = {
	"item_bat": 0.045, "item_blade": 0.025, "item_axe": 0.035, "item_pipe": 0.038,
}

static var _weapons: MeleeWeaponCatalog

## F-2 running zombie look (PROVISIONAL, docs/15 §38): reddish skin and
## clothes, upper body leaning forward.
const RUNNER_TINT: Color = Color(1.0, 0.66, 0.62)
const RUNNER_LEAN_RAD: float = 0.21
## A runner already seen upright takes (or loses) its lean over this time.
## PROVISIONAL (docs/15 ZR-09).
const RUNNER_LEAN_SEC: float = 0.4

## Source material -> its runner-tinted copy, shared by all runners.
static var _runner_materials: Dictionary[Material, Material] = {}

## Only selected surfaces get overrides. Cache keys never include an entity id.
static var _zombie_materials: Dictionary[Array, StandardMaterial3D] = {}

## Counts zombies as they become far, so that they take turns posing.
static var _far_turn: int = 0

var _zombie_id: String
var _pattern: String
var _zombie_look: Dictionary = {}
var _zombie_colors: Dictionary[String, Color] = {}
var _zombie_dead: bool = false
var _runner: bool = false
## A zombie of the Style A set: it has no dead colours.
var _style_a_zombie: bool = false
## What the colours are multiplied by now, and the running change of it.
var _shade: Color = Color.WHITE
var _shade_from: Color = Color.WHITE
var _shade_to: Color = Color.WHITE
var _shade_sec: float = 0.0
var _shade_left: float = 0.0
## While the shade changes: this actor's own materials -> their full colour.
var _shaded: Dictionary[StandardMaterial3D, Color] = {}
## A detailed survivor is shaded by an overlay instead (SurvivorParts).
var _shade_by_overlay: bool = false
var _shade_overlay: StandardMaterial3D
var _animation: AnimationPlayer
var _combat_model: Node3D
var _combat_origin: Vector3
var _combat_overlays: Dictionary[MeshInstance3D, Material] = {}
var _combat_stopped: bool = false
var _combat_speed: float = 1.0
var _combat_falling: bool = false
## Fall time so far, as CombatFeel clocked it (the cross-fade into lie).
var _fall_sec: float = 0.0
## The clip and moment the fall started from: a body that takes the fall
## over blends from the same pose.
var _fell_clip: StringName = &""
var _fell_at_sec: float = 0.0
var _combat_process_mode: AnimationMixer.AnimationCallbackModeProcess
## Far from the camera: posed by step_distance, not by the engine.
var _far: bool = false
var _far_frames: int = 0
## Clip time that passed since its last pose.
var _far_sec: float = 0.0
var _parts: Array[MeshInstance3D] = []
## One light mesh of a generic modular zombie, shown instead of _parts while
## _light. Null for everybody else and without the far model.
var _far_mesh: MeshInstance3D
var _light: bool = false
var _modular_scene: PackedScene
var _prone_feet: Dictionary[MeshInstance3D, int] = {}
var _locomotion: StringName = IDLE
var _one_shot: StringName = &""
var _rise_begun: bool = false
## Killed while getting up: it lies like the person it was, on its back.
var _on_back: bool = false
var _last_tick: int = -1
var _last_position: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _movement_left: float = 0.0
var _posture: StringName = &""
var _outfit: Dictionary[String, String] = {}
var _skeleton: Skeleton3D
var _weapon_attachment: BoneAttachment3D
var _weapon_pivot: Node3D
var _weapon: Node3D
var _weapon_id: String = ""
var _firearm_pivot: Node3D
var _firearm: Node3D
var _firearm_id: String = ""
var _attachments: PackedStringArray = []
## The end of the barrel or of what is on it, in the space of the gun.
var _muzzle: Vector3 = Vector3.ZERO
var _cook: CookPose
var _aim: AimPose
# Travel clips with a measured ground speed are played faster or slower to match
# the actor's speed. Empty for Style A models, which keeps their timing as it was.
var _stride_mps: Dictionary[StringName, float] = {}
var _run_from_mps: float = INF
var _speed_mps: float = 0.0


## Select client art from an entity ID and retain the legacy GLB as a fallback.
static func create(asset: String, entity_id: String = "", job_outfit: String = "", defer_zombie_look: bool = false) -> StyleAActor:
	var variant: String = asset
	if asset == "zombie":
		variant = ZOMBIE_VARIANTS[CharacterCapsuleLook.cosmetic_index(entity_id, "zombie", ZOMBIE_VARIANTS.size())]
	var pilot: PackedScene = StyleAModels.pilot_actor_scene_for(asset)
	var zombie: bool = asset == "zombie"
	var actor: StyleAActor = _instantiate_scene(pilot, zombie, zombie)
	if actor != null:
		actor._modular_scene = pilot
		if zombie:
			actor._zombie_id = entity_id
			actor._pattern = ModularZombieLook.pattern_for(entity_id)
			# Standalone viewers have no mirror. ClientView supplies the look after changed.
			if not defer_zombie_look:
				actor.apply_zombie_look(AppearanceCatalog.load_directory(), {}, MODEL_HEIGHT_M)
		actor._stride_mps = StyleAModels.pilot_stride_mps(StyleAModels.MODULAR_ZOMBIE if zombie else StyleAModels.MODULAR_PERSON)
		actor._run_from_mps = StyleAModels.pilot_run_from_mps(asset)
	if actor == null:
		actor = _instantiate("actors/" + variant, asset == "zombie")
	if actor == null:
		actor = _instantiate(asset, asset == "zombie")
	if actor != null and asset == "person":
		actor._select_outfit(entity_id, job_outfit)
		if actor._modular_scene == null:
			actor._show_parts("short")
		else:
			# Tools can pose a person before any character row is available.
			var defaults: PackedStringArray = ModularPersonLook.parts_for({}, actor._outfit)
			for part: MeshInstance3D in actor._parts:
				part.visible = defaults.has(str(part.name))
	return actor


static func _instantiate(asset: String, zombie: bool) -> StyleAActor:
	return _instantiate_scene(StyleAModels.actor_scene_for(asset), zombie)


static func _instantiate_scene(scene: PackedScene, zombie: bool, modular_zombie: bool = false) -> StyleAActor:
	if scene == null:
		return null
	var actor: StyleAActor = StyleAActor.new()
	actor.name = "StyleAActor"
	actor._style_a_zombie = zombie and not modular_zombie
	var model: Node = scene.instantiate()
	actor.add_child(model)
	# The imported scene root sits above the animated skeleton.
	actor._combat_model = model as Node3D
	if actor._combat_model != null:
		actor._combat_origin = actor._combat_model.position
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		actor.free()
		return null
	actor._animation = players[0] as AnimationPlayer
	var expected: Array = [IDLE, WALK, LIE, ATTACK] if zombie else [IDLE, WALK, RUN, LIE, PRONE, SWING]
	if modular_zombie:
		expected = ModularZombieLook.CLIPS.values()
	for clip: StringName in expected:
		if not actor._animation.has_animation(clip):
			actor.free()
			return null
	for role: StringName in [IDLE, WALK, RUN, CRAWL]:
		var clip: StringName = ModularZombieLook.clip_for(role) if modular_zombie else role
		if actor._animation.has_animation(clip):
			actor._animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	actor.set_process(false)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.mesh != null:
			actor._parts.append(part)
			var shape: int = part.find_blend_shape_by_name(PRONE_FEET_SHAPE)
			if shape >= 0:
				actor._prone_feet[part] = shape
	actor._configure_lod()
	if zombie and not modular_zombie:
		for part: MeshInstance3D in actor._parts:
			var palette: StandardMaterial3D = part.mesh.surface_get_material(0) as StandardMaterial3D
			if palette != null:
				palette.vertex_color_use_as_albedo = true
	elif not zombie:
		var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			actor._skeleton = skeletons[0] as Skeleton3D
	if actor._parts.is_empty():
		actor.free()
		return null
	actor._animation.animation_finished.connect(actor._on_animation_finished)
	# The GLB faces +Z. Gameplay yaw zero faces -Z.
	actor.rotation.y = PI
	return actor


func _configure_lod() -> void:
	var near_by_name: Dictionary[String, MeshInstance3D] = {}
	for part: MeshInstance3D in _parts:
		if not str(part.name).begins_with(LOD_PREFIX):
			near_by_name[str(part.name)] = part
	var distance_m: float = StyleAModels.actor_lod_distance_m()
	for far: MeshInstance3D in _parts:
		var name_text: String = str(far.name)
		if not name_text.begins_with(LOD_PREFIX):
			continue
		var near: MeshInstance3D = near_by_name.get(name_text.trim_prefix(LOD_PREFIX))
		if near == null:
			far.hide()
			continue
		near.custom_aabb = LOD_BOUNDS
		far.custom_aabb = LOD_BOUNDS
		near.visibility_range_end = distance_m
		far.visibility_range_begin = distance_m


## Keep roles unprefixed for pace, posture and combat state.
func _clip(role: StringName) -> StringName:
	return ModularZombieLook.clip_for(role) if is_modular_zombie() and not (_on_back and role == LIE) else role


func is_modular_zombie() -> bool:
	return not _pattern.is_empty()


## F-2: shows a zombie as a runner (tint and forward lean) or as a normal one.
func set_runner(on: bool) -> void:
	# A hit that killed it can be seen before the mirror calls it dead.
	if on == _runner or (on and _combat_falling):
		return
	_runner = on
	_apply_lean()
	_refresh_zombie_materials()


## A runner does not lean while it gets up: that would push the lying body
## into the ground.
func _lean_target() -> float:
	return RUNNER_LEAN_RAD if _runner and _one_shot != RISE else 0.0


func _is_lean_pending() -> bool:
	return _combat_model != null and not is_equal_approx(_combat_model.rotation.x, _lean_target())


## At once before it was ever posed and at the start of a rise, else over
## RUNNER_LEAN_SEC (_process).
func _apply_lean() -> void:
	if not _is_lean_pending():
		return
	if _last_tick < 0 or _one_shot == RISE:
		_combat_model.rotation.x = _lean_target()
	else:
		set_process(true)


## Changes the shade over `seconds`, of which `elapsed` are over.
func _fade_shade(from: Color, to: Color, seconds: float, elapsed: float = 0.0) -> void:
	if _shaded.is_empty():
		_own_materials(_shade)
	_shade_from = from
	_shade_to = to
	_shade_sec = seconds
	_shade_left = seconds
	_step_shade(elapsed)
	if _shade_left > 0.0:
		set_process(true)


## The shade without a change over time. One that already runs to it goes on.
## The 13-slot models have it in their materials: the caller applies those.
func settle_shade(dead: bool) -> void:
	var to: Color = DEAD_SHADE if dead else Color.WHITE
	if _shade_left > 0.0 and _shade_to == to:
		return
	_shade_left = 0.0
	_shaded.clear()
	_shade = to
	if _shade_by_overlay:
		_show_shade()


func _step_shade(delta: float) -> void:
	if _shade_left <= 0.0:
		return
	_shade_left = maxf(0.0, _shade_left - delta)
	_shade = _shade_from.lerp(_shade_to, 1.0 - _shade_left / _shade_sec) if _shade_left > 0.0 else _shade_to
	_show_shade()
	if _shade_left <= 0.0:
		_shaded.clear()
		# Zombies go back to the materials they share.
		_refresh_zombie_materials()


func _show_shade() -> void:
	for material: StandardMaterial3D in _shaded:
		material.albedo_color = _shaded[material] * _shade
	_show_far_colors()
	if not _shade_by_overlay:
		return
	if _shade != Color.WHITE and _shade_overlay != null:
		_shade_overlay.albedo_color = _shade
		return
	if _shade != Color.WHITE:
		_shade_overlay = StandardMaterial3D.new()
		_shade_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		_shade_overlay.albedo_color = _shade
	else:
		_shade_overlay = null
	# A hit flash in progress keeps its overlay and gives this one back.
	for part: MeshInstance3D in _parts:
		if _combat_overlays.has(part):
			_combat_overlays[part] = _shade_overlay
		else:
			part.material_overlay = _shade_overlay


## Copies of the shown materials, for this actor alone, to be shaded.
## `shown` is the shade their colours already have.
func _own_materials(shown: Color) -> void:
	_shaded.clear()
	if _shade_by_overlay:
		return
	var copies: Dictionary[StandardMaterial3D, StandardMaterial3D] = {}
	for part: MeshInstance3D in _parts:
		for surface: int in part.mesh.get_surface_count():
			var material := part.get_active_material(surface) as StandardMaterial3D
			if material == null:
				continue
			if not copies.has(material):
				copies[material] = material.duplicate() as StandardMaterial3D
				_shaded[copies[material]] = material.albedo_color / shown
			part.set_surface_override_material(surface, copies[material])


func is_runner() -> bool:
	return _runner


static func _runner_material(source: StandardMaterial3D) -> Material:
	if not _runner_materials.has(source):
		var tinted: StandardMaterial3D = source.duplicate() as StandardMaterial3D
		tinted.albedo_color = source.albedo_color * RUNNER_TINT
		_runner_materials[source] = tinted
	return _runner_materials[source]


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
			_locomotion = RUN if speed >= minf(run_mps, _run_from_mps) and _animation.has_animation(_clip(RUN)) else WALK
			# A long bite (or rise) must not slide along after the mirror resumes movement.
			if _one_shot == BITE or _one_shot == RISE:
				_one_shot = &""
				_apply_lean()
			_speed_mps = speed
			_movement_left = MOVEMENT_HOLD_SEC
			set_process(true)
		_last_tick = tick
		_last_position = at
	_yaw = yaw
	if _combat_falling:
		return
	_posture = posture
	rotation.x = -PI * 0.5 if posture == SLEEP else 0.0
	if _combat_stopped:
		return
	if posture != &"":
		_one_shot = &""
		_clear_weapon()
		rotation.y = _yaw + PI
		_play(_posture_clip(posture))
	elif _one_shot == &"":
		rotation.y = _yaw + PI
		_play(_locomotion)


## Draws the body between two snapshots. Clip and pace stay what sync_pose
## read from the snapshots; a strike or a fall keeps its own facing.
func show_between(at: Vector3, yaw: float) -> void:
	position = at
	if _one_shot == &"" and not _combat_falling and not _combat_stopped:
		rotation.y = yaw + PI


## Kneels at the fire that stands at `fire` (a world place) and holds `food`
## (an item definition id) over it, or kneels and works with its hands
## (`by_hand`, no fire), standing at `bench` or turned to the `garden` (world
## places; `harvests`: and picks what grew there); neither = gets up again. May
## be called every frame.
func tend(fire: Variant, food: String = "", by_hand: bool = false, bench: Variant = null, garden: Variant = null, harvests: bool = false) -> void:
	if not is_instance_valid(_cook) or _cook.is_queued_for_deletion():
		if fire == null and not by_hand:
			return
		_cook = CookPose.new(self)
		add_child(_cook)
	_cook.fire = fire
	_cook.by_hand = by_hand
	_cook.bench = bench
	_cook.garden = garden
	_cook.harvests = harvests
	if fire != null:
		_cook.set_food(food)


func _process(delta: float) -> void:
	if _movement_left > 0.0:
		_movement_left -= delta
		if _movement_left <= 0.0:
			_locomotion = IDLE
			if _posture == &"" and _one_shot == &"" and not _combat_stopped:
				_play(IDLE)
			elif _posture == PRONE and not _combat_stopped and not _combat_falling and _animation.assigned_animation == _clip(CRAWL):
				_play(PRONE)
	if not _combat_stopped:
		_step_shade(delta)
		if _is_lean_pending():
			_combat_model.rotation.x = move_toward(_combat_model.rotation.x, _lean_target(), RUNNER_LEAN_RAD / RUNNER_LEAN_SEC * delta)
	set_process(_movement_left > 0.0 or _shade_left > 0.0 or _is_lean_pending())


## Gets up from the ground, `elapsed_sec` into the clip. Once per actor: the
## mirror repeats the state with every snapshot. Without the clip it stands.
## Its colours come back from the shade of the body meanwhile.
func play_rise(elapsed_sec: float, yaw: float) -> void:
	if _rise_begun or _posture != &"" or _combat_falling:
		return
	_rise_begun = true
	var has_clip: bool = _animation.has_animation(_clip(RISE))
	var length: float = _animation.get_animation(_clip(RISE)).length if has_clip else RISE_SHADE_SEC
	# Sought to its very end, a clip never reports that it finished.
	if elapsed_sec >= length:
		return
	_fade_shade(DEAD_SHADE, Color.WHITE, length, elapsed_sec)
	if not has_clip:
		return
	_one_shot = RISE
	_apply_lean()
	rotation.y = yaw + PI
	_set_pace(1.0)
	_animation.play(_clip(RISE), 0.0)
	_animation.seek(elapsed_sec, true)


## The reliable event confirms contact, not the start of the windup.
func play_zombie_attack(wound_type: String, yaw: float) -> void:
	var role := ModularZombieLook.attack_role(wound_type) if is_modular_zombie() else ATTACK
	play_attack(role, yaw)
	if is_modular_zombie() and role == ATTACK and _one_shot == ATTACK:
		_animation.stop(true)
		_animation.play(_clip(ATTACK), 0.0)
		_animation.seek(ModularZombieLook.ATTACK_CONTACT_SEC, true)


## Display a weapon only for a swing with a server-confirmed weapon ID (or the
## ID of the item that is thrown).
func play_attack(clip: StringName, yaw: float, weapon_id: String = "") -> void:
	if _posture != &"" or not _animation.has_animation(_clip(clip)):
		return
	_one_shot = clip
	_apply_lean()
	_show_weapon(weapon_id if clip == SWING else "")
	rotation.y = yaw + PI
	if _animation.current_animation == _clip(clip):
		_animation.seek(0.0, true)
	else:
		_play(clip)


## Flash overlays leave the instance-specific skin and outfit materials in place.
func set_combat_flash(material: Material) -> void:
	_show_far_flash(material)
	if material == null:
		for part: MeshInstance3D in _combat_overlays:
			if is_instance_valid(part):
				part.material_overlay = _combat_overlays[part]
		_combat_overlays.clear()
		return
	for part: MeshInstance3D in _parts:
		if not _combat_overlays.has(part):
			_combat_overlays[part] = part.material_overlay
		part.material_overlay = material
	_react_to_hit()


## A model with a hit clip flinches once per flash. A swing or a pose is not interrupted.
func _react_to_hit() -> void:
	if _animation == null or not _animation.has_animation(_clip(HIT)):
		return
	if _posture != &"" or _combat_falling or _combat_stopped or _one_shot != &"":
		return
	_one_shot = HIT
	_play(HIT)


## A prone actor that is moving crawls when the model has a crawl clip.
func _posture_clip(posture: StringName) -> StringName:
	if posture == PRONE and _movement_left > 0.0 and _animation.has_animation(_clip(CRAWL)):
		return CRAWL
	return IDLE if posture == SLEEP else posture


func _pace_for(clip: StringName) -> float:
	if not _stride_mps.has(clip) or _speed_mps <= 0.0:
		return 1.0
	return clampf(_speed_mps / _stride_mps[clip], PACE_MIN, PACE_MAX)


func _set_pace(pace: float) -> void:
	if _combat_stopped:
		_combat_speed = pace
	else:
		_animation.speed_scale = pace


## Displace only the imported model. Snapshots still own the actor root position.
func set_combat_offset(world_offset: Vector3) -> void:
	if _combat_model != null:
		var local_offset: Vector3 = global_basis.inverse() * world_offset if is_inside_tree() else Vector3.ZERO
		_combat_model.position = _combat_origin + local_offset


## A confirmed local hit starts at the contact key of the swing that just played.
func seek_swing_contact(seconds: float) -> void:
	if _one_shot != SWING:
		return
	_animation.stop(true)
	_animation.play(SWING, 0.0)
	_animation.seek(minf(seconds, _animation.current_animation_length), true)


## Once per drawn frame, for generic zombies only: farther from the camera than
## actor_lod_distance_m, a new pose every `pose_frames` frames with all the time
## that passed; near again `margin_m` closer (docs/15 ZL-01, ZL-02).
func step_distance(delta: float, distance_m: float, pose_frames: int, margin_m: float) -> void:
	# A fall has its own clock. The time of a hitstop is not played.
	if _combat_falling or _combat_stopped:
		return
	# A lying body stops by itself.
	if _posture == LIE or distance_m <= StyleAModels.actor_lod_distance_m() - (margin_m if _far else 0.0):
		_leave_far(delta)
		return
	if not _far:
		_far = true
		_far_sec = 0.0
		_far_frames = _far_turn % pose_frames
		_far_turn += 1
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_far_sec += delta
	_far_frames += 1
	if _far_frames >= pose_frames:
		_far_frames = 0
		var elapsed: float = _far_sec
		_far_sec = 0.0
		_animation.advance(elapsed)


## Shows the light mesh instead of the parts, or the parts again. An actor
## without a light mesh keeps its parts.
func show_light(light: bool) -> void:
	if light != _light:
		_light = light
		_show_parts_or_light()


func is_light() -> bool:
	return _light


## Lies dead or is falling dead.
func is_down() -> bool:
	return _posture == LIE


func _show_parts_or_light() -> void:
	for part: MeshInstance3D in _parts:
		part.visible = not _light or _far_mesh == null
	if _far_mesh != null:
		_far_mesh.visible = _light


## The engine plays the clip again, from where it should be by now.
func _leave_far(delta: float = 0.0) -> void:
	if not _far:
		return
	_far = false
	_animation.advance(_far_sec + delta)
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


## Pause this AnimationPlayer and restore its previous speed once released.
func set_combat_hitstop(active: bool) -> void:
	if _animation == null or active == _combat_stopped:
		return
	_combat_stopped = active
	if active:
		_combat_speed = _animation.speed_scale
		_animation.speed_scale = 0.0
	else:
		_animation.speed_scale = _combat_speed


## Only an actor that was already visible falls: with its die clip when it
## stands, else (prone, no such clip) by a blend into the imported lying pose.
## A body that takes the place of `from` goes on with its fall, if there is one.
func begin_combat_fall(duration: float, from: StyleAActor = null) -> bool:
	if _animation == null or _last_tick < 0 or _combat_falling or _animation.assigned_animation == _clip(LIE):
		return false
	var dies: bool = _posture == &"" or is_modular_zombie()
	_leave_far()
	if from != null:
		if not from._combat_falling:
			return false
		dies = from._animation.assigned_animation == from._clip(DIE)
		_animation.play(from._fell_clip, 0.0)
		_animation.seek(from._fell_at_sec, true)
	_fell_clip = _animation.assigned_animation
	_fell_at_sec = _animation.current_animation_position if _animation.is_playing() else 0.0
	_combat_falling = true
	_fall_sec = 0.0
	if not _stride_mps.is_empty():
		_set_pace(1.0)
	_posture = LIE
	_set_prone_feet(false)
	_on_back = _one_shot == RISE and _animation.current_animation_position < _animation.current_animation_length * RISE_LOW_SHARE
	_one_shot = &""
	_clear_weapon()
	_combat_process_mode = _animation.callback_mode_process
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	dies = dies and not _on_back and _animation.has_animation(_clip(DIE))
	if dies:
		_animation.play(_clip(DIE), BLEND_SEC)
	else:
		# Keep the short pose clip at its first key while the cross-fade advances.
		_animation.play(_clip(LIE), duration, 0.0)
	if from != null:
		advance_combat_fall(from._animation.current_animation_position if dies else from._fall_sec)
		# A step weighs the blend as it was before it: show the weight after it.
		_animation.advance(0.0)
		if from._shade_left > 0.0:
			_fade_shade(from._shade_from, from._shade_to, from._shade_sec, from._shade_sec - from._shade_left)
		return true
	# It loses the runner tint with its life: not in one frame either.
	var shade: Color = _shade * (RUNNER_TINT if _runner else Color.WHITE)
	set_runner(false)
	_fade_shade(shade, Color.WHITE if _style_a_zombie else DEAD_SHADE, _animation.current_animation_length if dies else duration)
	return true


## The client effect clock gives the fall only time outside hitstop.
func advance_combat_fall(delta: float) -> void:
	_fall_sec += delta
	_animation.advance(delta)


func combat_fall_sec() -> float:
	return _fall_sec


## What is left of the die clip. 0 when it does not fall with that clip.
func die_left_sec() -> float:
	if not _combat_falling or _animation.assigned_animation != _clip(DIE):
		return 0.0
	return _animation.current_animation_length - _animation.current_animation_position


## Hold the full lying pose after the transition and restore normal processing.
func finish_combat_fall() -> void:
	if not _combat_falling:
		return
	if _animation.assigned_animation == _clip(DIE):
		# CombatFeel clocks the first 0.26s outside hitstop. Let the rest
		# of the baked fall finish at normal speed before holding lie.
		_animation.callback_mode_process = _combat_process_mode
		return
	_combat_falling = false
	_animation.stop(true)
	_animation.play(_clip(LIE), 0.0)
	_animation.advance(0.0)
	_animation.stop(true)
	_animation.callback_mode_process = _combat_process_mode


func _on_animation_finished(clip: StringName) -> void:
	if _combat_falling and clip == _clip(DIE):
		_combat_falling = false
		_animation.callback_mode_process = _combat_process_mode
		# The two poses differ a little: blend, played slowly enough that the
		# one-frame pose clip outlasts the blend and then stops by itself.
		_animation.play(_clip(LIE), BLEND_SEC, _animation.get_animation(_clip(LIE)).length / (BLEND_SEC * LIE_BLEND_ROOM))
		return
	if _one_shot != &"" and clip == _clip(_one_shot):
		_one_shot = &""
		_apply_lean()
		_clear_weapon()
		rotation.y = _yaw + PI
		_play(_locomotion)


## Puts the gun `firearm_id` into the right hand (F-17); a detailed survivor
## raises it (AimPose). The model is items/<firearm_id>.glb (origin = grip,
## muzzle -Z, up +Y); a box until that exists.
## `attachments`: what is on it (GunAttachments); others on the same gun change
## nothing else about it.
func show_firearm(firearm_id: String, attachments: PackedStringArray = []) -> void:
	if firearm_id == _firearm_id:
		if _firearm != null and attachments != _attachments:
			_put_on(attachments)
			if is_instance_valid(_aim):
				_aim.set_attachments(attachments)
		return
	hide_firearm()
	var hand: int = _skeleton.find_bone(RIGHT_HAND_BONE) if _skeleton != null else -1
	if firearm_id.is_empty() or hand < 0:
		return
	if _firearm_pivot == null:
		var attachment := BoneAttachment3D.new()
		attachment.name = FIREARM_ATTACHMENT_NAME
		attachment.bone_name = RIGHT_HAND_BONE
		_skeleton.add_child(attachment)
		_firearm_pivot = Node3D.new()
		# The body faces +Z, a gun's muzzle -Z: half a turn. A detailed survivor
		# rests with the arms out: there the fingers point where the muzzle does.
		var rest: Basis = Basis(Vector3.UP, PI)
		if _skeleton.find_bone(BodyPose.BONE + "Hips") >= 0:
			var up: Vector3 = GRIP_DIRECTION.normalized()
			rest = Basis(up.cross(Vector3.RIGHT), up, Vector3.RIGHT)
		_firearm_pivot.basis = _skeleton.get_bone_global_rest(hand).basis.inverse() * rest
		attachment.add_child(_firearm_pivot)
	_firearm = firearm_model(firearm_id)
	_firearm.name = FIREARM_MODEL_NAME
	_firearm_pivot.add_child(_firearm)
	_firearm_id = firearm_id
	_put_on(attachments)
	if not is_instance_valid(_aim) or _aim.is_queued_for_deletion():
		_aim = AimPose.new(self)
		if _aim._rig == null:
			_aim.free()
			return
		add_child(_aim)
	_aim.set_gun(_firearm, attachments)


func _put_on(attachments: PackedStringArray) -> void:
	_attachments = attachments.duplicate()
	GunAttachments.put_on(_firearm, attachments)
	_muzzle = AimPose.shape_of(_firearm)[AimPose.MUZZLE]


## A shot with the gun in the hand (docs/11 §2.28); `emptied`: the last round.
func fire_firearm(firearm: FirearmDefinition, emptied: bool) -> void:
	if is_instance_valid(_aim) and _firearm != null:
		_aim.fire(firearm, emptied)


## The hands load the gun within `sec` (docs/11 §2.27): `rounds` go in;
## `emptied`: none was left, so it is closed after that.
func start_reload(sec: float, emptied: bool, rounds: int) -> void:
	if is_instance_valid(_aim) and _firearm != null:
		_aim.start_reload(sec, emptied, rounds)


## The left hand works at `slot` of the gun for `sec` (docs/11 §2.29); `after`: what
## is on the gun when it is done.
func start_fitting(sec: float, slot: String, after: PackedStringArray = []) -> void:
	if is_instance_valid(_aim) and _firearm != null:
		_aim.start_fitting(sec, slot, after)


## No round is in the gun that is taken in the hand, or there are some.
func set_firearm_emptied(emptied: bool) -> void:
	if is_instance_valid(_aim) and _firearm != null:
		_aim.set_emptied(emptied)


## Its hands load a gun or put something on it.
func is_reloading() -> bool:
	return is_instance_valid(_aim) and _aim.is_reloading()


func gun_kick_rad() -> float:
	return _aim.kick_rad() if is_instance_valid(_aim) and _firearm != null else 0.0


## `ready_sec`: AimPose.stop_reload.
func stop_reload(ready_sec: float = 0.0) -> void:
	if is_instance_valid(_aim):
		_aim.stop_reload(ready_sec)


## Where the muzzle of the gun in the hand is (world), by the pose of this
## frame; INF without a gun.
func gun_muzzle() -> Vector3:
	if _firearm == null or not is_inside_tree():
		return Vector3.INF
	var hand: Transform3D = _skeleton.get_bone_global_pose(_skeleton.find_bone(RIGHT_HAND_BONE))
	return _skeleton.global_transform * hand * _firearm_pivot.transform * _muzzle


## A pose is laid over the clip now, so the arms do not hang.
func has_pose() -> bool:
	return get_children().any(func(child: Node) -> bool: return child is BodyPose and (child as BodyPose).amount() > 0.0)


func hide_firearm() -> void:
	if _firearm != null:
		_firearm.free()
		_firearm = null
	_firearm_id = ""
	_attachments = []


## The gun shown in the hand ("" = none).
func shown_firearm_id() -> String:
	return _firearm_id


func shown_attachments() -> PackedStringArray:
	return _attachments


static func firearm_model(firearm_id: String) -> Node3D:
	# The CC0 piece keeps its sockets.
	var cc0: PackedScene = StyleAModels.cc0_scene_for("items/" + firearm_id)
	if cc0 != null:
		return cc0.instantiate() as Node3D
	var held: MeshInstance3D = _held_mesh(firearm_id)
	if held != null:
		return held
	var box := BoxMesh.new()
	box.size = FIREARM_BOX_SIZE
	var fallback := MeshInstance3D.new()
	fallback.mesh = box
	fallback.position = Vector3(0.0, FIREARM_BOX_SIZE.y * 0.5, FIREARM_BOX_GRIP_FROM_REAR_M - FIREARM_BOX_SIZE.z * 0.5)
	return fallback


func _show_weapon(weapon_id: String) -> void:
	if weapon_id == _weapon_id:
		return
	_clear_weapon()
	if weapon_id.is_empty() or _skeleton == null:
		return
	var hand: int = _skeleton.find_bone(RIGHT_HAND_BONE)
	if hand < 0:
		return
	if _weapons == null:
		_weapons = MeleeWeaponCatalog.load_directory()
	var definition: MeleeWeaponDefinition = _weapons.get_definition(weapon_id)
	# What is thrown (a grenade) is no weapon of the catalog but an item.
	var item_id: String = definition.item_definition_id if definition != null else weapon_id
	var model: Node3D = _weapon_model(item_id) if not item_id.is_empty() else null
	if model == null:
		return
	if _weapon_attachment == null:
		_weapon_attachment = BoneAttachment3D.new()
		_weapon_attachment.name = WEAPON_ATTACHMENT_NAME
		_weapon_attachment.bone_name = RIGHT_HAND_BONE
		_skeleton.add_child(_weapon_attachment)
		var up: Vector3 = GRIP_DIRECTION.normalized()
		var socket_basis := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
		var rest_inverse: Basis = _skeleton.get_bone_global_rest(hand).basis.inverse()
		_weapon_pivot = Node3D.new()
		_weapon_pivot.transform = Transform3D(rest_inverse * socket_basis, rest_inverse * (-up * GRIP_INSET_M))
		_weapon_attachment.add_child(_weapon_pivot)
	model.name = WEAPON_MODEL_NAME
	_weapon_pivot.add_child(model)
	_weapon_id = weapon_id
	_weapon = model


## The mesh the ground shows for the item, colours included; null without a model.
static func _held_mesh(definition_id: String) -> MeshInstance3D:
	var mesh: Mesh = StyleAModels.mesh_for("items/" + definition_id)
	if mesh == null:
		return null
	var held := MeshInstance3D.new()
	held.mesh = mesh
	return held


static func _weapon_model(definition_id: String) -> Node3D:
	var held: MeshInstance3D = _held_mesh(definition_id)
	if held != null:
		held.transform = HELD_POSES.get(definition_id, FRONT_FIRST)
		var holder := Node3D.new()
		holder.add_child(held)
		return holder
	var representative: String = REPRESENTATIVES.get(definition_id, "")
	if representative.is_empty():
		return null
	var mesh: Mesh = StyleAModels.mesh_for(representative)
	if mesh == null:
		return null
	var fallback := MeshInstance3D.new()
	fallback.mesh = mesh
	var grip_end := Vector3(mesh.get_aabb().position.x, FLOOR_GRIP_HEIGHT_M[representative], 0.0)
	fallback.basis = Basis(Vector3.BACK, PI * 0.5)
	fallback.position = -(fallback.basis * grip_end)
	return fallback


## What the swing holds leaves the hand (a thrown grenade).
func let_go() -> void:
	_clear_weapon()


func _clear_weapon() -> void:
	if _weapon != null:
		_weapon.free()
		_weapon = null
	_weapon_id = ""


func _play(clip: StringName) -> void:
	if not _stride_mps.is_empty():
		_set_pace(_pace_for(clip))
	var animation := _clip(clip)
	if _animation.assigned_animation == animation:
		return
	_set_prone_feet(clip == PRONE)
	# The imported poses are one frame long. Apply the full pose before it stops.
	if clip == LIE or clip == PRONE:
		_animation.play(animation, 0.0)
		_animation.advance(0.0)
	else:
		_animation.play(animation, BLEND_SEC)


func _set_prone_feet(active: bool) -> void:
	for part: MeshInstance3D in _prone_feet:
		part.set_blend_shape_value(_prone_feet[part], 1.0 if active else 0.0)


# Release the instance-specific overrides while every mesh is still alive.
# The headless renderer can otherwise query a freed material during teardown.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	set_combat_flash(null)
	for part: MeshInstance3D in _parts:
		if is_instance_valid(part):
			_release_overrides(part)
	if is_instance_valid(_far_mesh):
		_far_mesh.material_override = null


static func _release_overrides(part: MeshInstance3D) -> void:
	for surface: int in part.mesh.get_surface_count():
		if part.get_surface_override_material(surface) != null:
			part.set_surface_override_material(surface, null)


func _select_outfit(entity_id: String, job_outfit: String) -> void:
	_outfit = PersonOutfit.pick(entity_id, job_outfit)


func _show_parts(hairstyle: String) -> void:
	var hair_part: String = HAIR_PARTS.get(hairstyle, hairstyle)
	for part: MeshInstance3D in _parts:
		var part_name: String = str(part.name).trim_prefix(LOD_PREFIX)
		var slot: String = part_name.get_slice("_", 0)
		if slot == "hair":
			part.visible = part_name == "hair_" + hair_part
		elif _outfit.has(slot):
			part.visible = part_name == slot + "_" + _outfit[slot] and (slot != "hat" or HAT_HAIR.has(hairstyle))


## All modular parts are siblings with the same relative skeleton path. Recover
## absent pieces without replacing the live rig, attachments or animation clock.
func _apply_modular_parts(selection: Dictionary) -> void:
	var wanted: PackedStringArray = ModularPersonLook.parts_for(selection, _outfit)
	var weights: Dictionary = ModularPersonLook.shapes_for(selection)
	var parent: Node = _parts[0].get_parent()
	var flash: Material = _parts[0].material_overlay if not _combat_overlays.is_empty() else null
	var kept: Array[MeshInstance3D] = []
	for part: MeshInstance3D in _parts:
		var slot: int = wanted.find(str(part.name))
		if slot >= 0:
			wanted.remove_at(slot)
			kept.append(part)
		else:
			_combat_overlays.erase(part)
			_prone_feet.erase(part)
			part.material_overlay = null
			_release_overrides(part)
			part.free()
	if not wanted.is_empty():
		var fresh: Node = _modular_scene.instantiate()
		for node: Node in fresh.find_children("*", "MeshInstance3D", true, false):
			if not wanted.has(str(node.name)):
				continue
			var part := node as MeshInstance3D
			part.owner = null
			part.get_parent().remove_child(part)
			parent.add_child(part)
			kept.append(part)
			if flash != null:
				_combat_overlays[part] = part.material_overlay
				part.material_overlay = flash
		fresh.free()
	_parts = kept
	for part: MeshInstance3D in _parts:
		_set_shapes(part, weights)
	if is_modular_zombie():
		_apply_far_mesh("far__f" if selection.get("sex") == "female" else "far__m", parent)
		if _far_mesh != null:
			_set_shapes(_far_mesh, weights)
			_show_far_flash(flash)
	_show_parts_or_light()


static func _set_shapes(part: MeshInstance3D, weights: Dictionary) -> void:
	for key: String in ModularPersonLook.SHAPE_KEYS:
		var index: int = part.find_blend_shape_by_name(key)
		if index >= 0:
			part.set_blend_shape_value(index, weights.get(key, 0.0))


## Built with the parts, so that a switch only shows and hides. Not switched
## by the engine's visibility range: it knows no "nearest few" (docs/15 ZL-06).
func _apply_far_mesh(mesh_name: String, parent: Node) -> void:
	if _far_mesh != null and _far_mesh.name != mesh_name:
		_far_mesh.free()
		_far_mesh = null
	if _far_mesh == null:
		_far_mesh = FarZombieLook.create(mesh_name)
		if _far_mesh != null:
			parent.add_child(_far_mesh)
			_far_mesh.custom_aabb = LOD_BOUNDS
			_far_mesh.set_instance_shader_parameter(FarZombieLook.PATTERN, ModularZombieLook.PATTERNS.find(_pattern))
	for part: MeshInstance3D in _parts:
		part.custom_aabb = LOD_BOUNDS if _far_mesh != null else AABB()
	if _far_mesh != null:
		_far_mesh.set_instance_shader_parameter(FarZombieLook.SHOWN_PARTS, FarZombieLook.mask_for(_parts))


## Takes the colours from the near parts, so that both always show the same.
func _show_far_colors() -> void:
	if _far_mesh == null:
		return
	for part: MeshInstance3D in _parts:
		for surface: int in part.mesh.get_surface_count():
			var key: String = ModularPersonLook.material_key(part.name, part.mesh.surface_get_material(surface).resource_name)
			if FarZombieLook.COLORS.has(key):
				_far_mesh.set_instance_shader_parameter(FarZombieLook.COLORS[key], (part.get_active_material(surface) as StandardMaterial3D).albedo_color)


## An overlay would also draw the parts that are not worn.
func _show_far_flash(material: Material) -> void:
	if is_instance_valid(_far_mesh):
		var flash := material as BaseMaterial3D
		_far_mesh.set_instance_shader_parameter(FarZombieLook.FLASH, flash.albedo_color if flash != null else Color.TRANSPARENT)


## Remember the received value, including the empty generic marker. Movement
## snapshots and equal replacement dictionaries do not rebuild the outfit.
func apply_zombie_look(catalog: AppearanceCatalog, look: Dictionary, height_m: float, dead: bool = false) -> void:
	# A turned detailed survivor (SurvivorParts.turn_into_zombie) has no
	# modular parts to swap: SurvivorParts shows its look.
	if not is_modular_zombie() or _modular_scene == null:
		return
	var changed: bool = _zombie_colors.is_empty() or look != _zombie_look
	if not changed and dead == _zombie_dead:
		return
	if changed:
		_zombie_look = look.duplicate(true)
		var resolved := ZombieLook.generic_for(_zombie_id, catalog) if look.is_empty() else look
		_outfit.assign(resolved["outfit"])
		var selection := catalog.restore_selection(resolved["appearance"])
		_apply_modular_parts(selection)
		var height := _option(catalog, selection, "height")
		scale.y = height_m * (height.scale if height != null else 1.0) / MODEL_HEIGHT_M
		_zombie_colors = ModularZombieLook.colors_for(catalog, selection, _outfit)
	_zombie_dead = dead
	settle_shade(dead)
	_refresh_zombie_materials()


## Recompute from the original GLB so removing runner tint restores the look.
func _refresh_zombie_materials() -> void:
	if _zombie_colors.is_empty() and not _style_a_zombie:
		return
	# While the shade changes the materials are its full colours.
	var dead: bool = _zombie_dead and _shade_left <= 0.0
	for part: MeshInstance3D in _parts:
		for surface: int in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			if _style_a_zombie:
				part.set_surface_override_material(surface, _runner_material(source) if _runner else null)
				continue
			var name_key := ModularPersonLook.material_key(part.name, source.resource_name)
			var tint := ModularPersonLook.surface_color(name_key, source.albedo_color, _zombie_colors, 1.0, dead)
			if _runner and not _zombie_dead:
				tint *= RUNNER_TINT
			part.set_surface_override_material(surface, _zombie_material(source, _pattern, tint, name_key))
	if _shade_left > 0.0:
		_own_materials(Color.WHITE)
		_show_shade()
	else:
		_show_far_colors()


static func _zombie_material(source: StandardMaterial3D, pattern: String, tint: Color, name_key: String) -> StandardMaterial3D:
	var id := source.resource_name
	var detail := ModularZombieLook.detail_path(id, pattern)
	# Eye, hair and accessories are shared across all three patterns.
	var key: Array = [source, "" if detail.is_empty() else pattern, tint, name_key]
	if _zombie_materials.has(key):
		return _zombie_materials[key]
	var material := source.duplicate() as StandardMaterial3D
	material.albedo_color = tint
	ModularPersonLook.apply_cutout(material, name_key)
	if id == "eye":
		material.albedo_texture = load(ModularZombieLook.EYE_PATH) as Texture2D
	elif not detail.is_empty():
		material.detail_enabled = true
		material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
		material.detail_albedo = load(detail) as Texture2D
		var normal := ModularZombieLook.detail_path(id, pattern, true)
		if not normal.is_empty():
			material.detail_normal = load(normal) as Texture2D
	_zombie_materials[key] = material
	return material


## Appearance changes infrequently. Instance-only overrides preserve shared GLBs.
func apply_appearance(catalog: AppearanceCatalog, selection: Dictionary, height_m: float, alpha: float = 1.0, dead: bool = false) -> void:
	var height: AppearanceOption = _option(catalog, selection, "height")
	var width: float = 1.0
	if _modular_scene != null:
		_apply_modular_parts(catalog.restore_selection(selection))
	else:
		var build: AppearanceOption = _option(catalog, selection, "body_type")
		var hair: AppearanceOption = _option(catalog, selection, "hair_style")
		width = build.scale if build != null else 1.0
		_show_parts(hair.option_id if hair != null else "short")
	scale = Vector3(width, height_m * (height.scale if height != null else 1.0) / MODEL_HEIGHT_M, width)
	settle_shade(dead)
	var baked_dead: bool = dead and _shade_left <= 0.0
	var colors: Dictionary[String, Color] = ModularPersonLook.colors_for(catalog, selection, _outfit)
	var materials: Dictionary[String, Material] = {}
	for part: MeshInstance3D in _parts:
		for surface: int in range(part.mesh.get_surface_count()):
			var source: StandardMaterial3D = part.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			# Several sources may share a name (Style A), and beards split one source.
			var name_key: String = ModularPersonLook.material_key(part.name, source.resource_name)
			var key: String = "%d:%s" % [source.get_instance_id(), name_key]
			if materials.has(key):
				part.set_surface_override_material(surface, materials[key])
				continue
			var tint: Color = ModularPersonLook.surface_color(name_key, source.albedo_color, colors, alpha, baked_dead)
			if tint.is_equal_approx(source.albedo_color):
				materials[key] = null
				part.set_surface_override_material(surface, null)
				continue
			var material: StandardMaterial3D = source.duplicate() as StandardMaterial3D
			material.albedo_color = tint
			ModularPersonLook.apply_cutout(material, name_key)
			if tint.a < 1.0:
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			materials[key] = material
			part.set_surface_override_material(surface, material)
	if _shade_left > 0.0:
		_own_materials(Color.WHITE)
		_show_shade()


static func _option(catalog: AppearanceCatalog, selection: Dictionary, slot_id: String) -> AppearanceOption:
	var slot: AppearanceSlot = catalog.get_slot(slot_id)
	if slot == null:
		return null
	var chosen: AppearanceOption = slot.get_option(str(selection.get(slot_id, "")))
	return chosen if chosen != null else slot.get_option(slot.default_option_id)
