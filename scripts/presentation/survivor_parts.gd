class_name SurvivorParts
extends RefCounted
## The detailed survivor model: the fitting room, the creation preview and,
## from C plan 3D, every player with a detailed look (ClientView). It only
## changes its own actor and that actor's private materials.

const MODELS: Dictionary[String, String] = {
	"male": "res://assets/models/realpilot/survivor_parts/parts_male.glb",
	"female": "res://assets/models/realpilot/survivor_parts/parts_female.glb",
}
const DETAIL: Shader = preload("res://scripts/presentation/survivor_detail.gdshader")
const SWAY = preload("res://scripts/presentation/survivor_sway_data.gd")
const PACKED_HAIR_GAIN := 0.28
## A model is read once and kept. Without a holder it went with the last person
## of its sex, and reading it again takes over half a second.
static var _scenes: Dictionary[String, PackedScene] = {}
const TINTS: Dictionary[String, Color] = {
	"olive": Color("727949"), "red": Color("b13534"), "blue": Color("487aa2"),
	"black": Color("2e333a"), "gray": Color("bab9b4"), "blond": Color("c19a65"),
	"brown": Color("75412b")
}
const FEMALE_SCALE: float = 1.68 / 1.80
const HEIGHT_RANGE: float = 0.05
## How far the top end of a slider moves the hand skin out along the arm, metres
## (tools/blender/survivor_shapes.py; measured on both models).
const HAND_SLIDE_M: Dictionary[String, float] = {"frame": 0.016, "muscle": 0.0211, "shoulders": 0.0267, "arms": 0.0339}
## How far arm_room at 1 moves the skin of the palm outwards in the idle clip, metres
## (tools/blender/survivor_idle.py; measured on both models).
const PALM_ROOM_M: float = 0.163
# Extra room for the longer athletic shirt at maximum hip and waist width.
const BASE_ARM_LIMIT: float = 1.07
const SKIN_PARTS: PackedStringArray = ["face", "arm_original", "hands", "wrist_bridge", "neck_liner"]
const ONE_SIDED: PackedStringArray = ["age", "fat", "muscle", "freckles"]
## Height of the unscaled male model in its rest pose (crown, hair included).
const MODEL_HEIGHT_M: float = 1.80
const CROUCH_CLIP: StringName = &"crouch_walk"
## C plan step 4: shader surfaces with UV2 wear coordinates (1 skin,
## 2 cloth, shoes and gloves); every other part shows no wear.
const WEAR_SKIN: PackedStringArray = ["face", "arm_original", "hands", "wrist_bridge", "body_forearm", "neck_liner", "body_shin"]
const WEAR_CLOTH: PackedStringArray = ["outer_original", "top_tee", "top_hoodie", "top_base", "top_hood",
		"bottom_original", "bottom_shorts", "bottom_base", "ankle_bridge", "waist_bridge",
		"shoes_original", "shoes_sneakers", "gloves_half", "gloves_work"]
## The crop trim left at the longest growth (1 = freshly cut).
const CROP_TRIM_GROWN: float = 0.35
## C plan step 5: parts outside the wear surfaces that still turn (shader
## turned_eyes / turned_scalp).
const TURNED_EYES: String = "eyes"
const TURNED_SCALP: String = "hair_original"

var actor: StyleAActor
var sex: String
var _materials: Dictionary[String, ShaderMaterial] = {}
var _moving_parts: Array[MeshInstance3D] = []
var _shape_indices: Array[int] = []
var _channels: Array[int] = []
var _gains: Array[float] = []
var _moving := false
# What the last apply() showed, so a clip change re-applies the same look.
var _values: Dictionary = {}
var _at_rest := true
var _crouched := false
var _kneeling := false
var _skin: Skin
var _hand_slide := 0.0
var _room := 0.0
# The visible wear (a SurvivorGrooming document, {} = clean); kept across
# looks and clips like _values.
var _wear: Dictionary = {}
# C plan step 5: 0 = a living survivor, 1..3 = ModularZombieLook pattern
# a..c of the zombie this survivor became (turn_into_zombie).
var _turned_pattern: int = 0
var _turned_runner := false
## How many times apply() ran (tests: a snapshot must not apply again).
var apply_count: int = 0


## Starts reading both models on another thread, so that the first person of a
## sex to come by does not stop the game. Without a window it reads here: the
## engine's headless renderer breaks when two threads make meshes.
static func read_ahead() -> void:
	for model: String in MODELS:
		if DisplayServer.get_name() == "headless":
			_scene(model)
		elif not _scenes.has(model) and ResourceLoader.load_threaded_get_status(MODELS[model]) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(MODELS[model])


## Waits for the rest of a reading that has begun; reads here when none has.
static func _scene(model: String) -> PackedScene:
	if not _scenes.has(model):
		var begun: bool = ResourceLoader.load_threaded_get_status(MODELS[model]) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		_scenes[model] = (ResourceLoader.load_threaded_get(MODELS[model]) if begun else load(MODELS[model])) as PackedScene
	return _scenes[model]


## Reject an unknown model before any resource path lookup.
static func create(model: String) -> SurvivorParts:
	if not MODELS.has(model):
		return null
	var instance := SurvivorParts.new()
	instance.sex = model
	instance.actor = StyleAActor._instantiate_scene(_scene(model), false)
	if instance.actor == null:
		push_error("[survivor] cannot instantiate " + model)
		return null
	instance.actor.rotation.y = 0.0
	instance.actor._shade_by_overlay = true
	# The morph importer can leave vertex colour disabled, including iris pigment.
	# Keep shared GLB resources untouched, even for two simultaneous previews.
	for part: MeshInstance3D in instance.actor._parts:
		var source := part.mesh.surface_get_material(0) as StandardMaterial3D
		if source != null and not source.vertex_color_use_as_albedo:
			var palette := source.duplicate() as StandardMaterial3D
			palette.vertex_color_use_as_albedo = true
			part.set_surface_override_material(0, palette)
	instance.actor._animation.mixer_applied.connect(instance._sample_sway)
	instance.actor._animation.mixer_applied.connect(instance._fit_grip)
	instance.apply({})
	return instance


## Hidden pieces stay on one skeleton so a change never restarts the current clip.
## `beard_growth` > 0 shows stubble on a man who chose no beard.
static func visible_names(model: String, values: Dictionary, beard_growth: float = 0.0) -> PackedStringArray:
	var outer: bool = values.get("outer", "original") == "original"
	var top := str(values.get("top", "tee"))
	var bottom := str(values.get("bottom", "original"))
	var shoes := str(values.get("shoes", "original"))
	var trousers: bool = bottom == "original"
	var names := PackedStringArray(["face", "eyes", "hair_original", "hands",
			"bottom_" + bottom, "shoes_" + shoes])
	if outer:
		names.append_array(PackedStringArray(["outer_original", "arm_original"]))
	else:
		names.append_array(PackedStringArray(["neck_liner", "wrist_bridge", "top_" + top]))
		if top == "hoodie":
			if values.get("neck", "none") != "scarf":
				names.append("top_hood")
		else:
			names.append("body_forearm")
		if trousers:
			names.append("waist_bridge")
	if not trousers:
		names.append("body_shin")
		names.append("ankle_bridge")
	if model == "female" and values.get("hair", "original") != "original":
		names.append("hair_nape")
		if outer:
			names.append("hood_inset")
	if values.get("hair", "original") == "long":
		names.append("hair_long")
	if values.get("bag", "none") == "pack":
		names.append("webbing_" + ("jacket" if outer else top))
	for slot: String in ["brow", "beard", "hat", "mask", "glasses", "bag", "gloves", "neck", "wrist", "ears"]:
		var option := str(values.get(slot, "original" if slot == "brow" else "none"))
		if slot == "brow" and option == "original" and values.get("brow_color", "original") != "original":
			option = "straight"
		if option in ["none", "original"]:
			continue
		if slot == "beard" and (model != "male" or values.get("mask", "none") != "none"):
			continue
		names.append(slot + "_" + option)
	if beard_growth > 0.0 and model == "male" and values.get("beard", "none") == "none" and values.get("mask", "none") == "none":
		names.append("beard_stubble")
	return names


static func _amount(values: Dictionary, key: String) -> float:
	var value := float(values.get(key, 0.0))
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0 if ONE_SIDED.has(key) else -1.0, 1.0)


## Account for the extra fabric at the hip. Negative adjustments are smaller
## so a narrow character's thumbs still clear the pockets.
func _arm_room(values: Dictionary) -> float:
	var room := 0.16 * _amount(values, "frame") + 0.36 * _amount(values, "fat")
	room += 0.12 * _amount(values, "muscle") + 0.17 * _amount(values, "waist")
	room += 0.22 * _amount(values, "hips")
	# The flared hem of the female shirt sits outside the jacket at the hips.
	if values.get("outer", "original") != "original":
		room += 0.13 if sex == "female" else 0.0
	if values.get("gloves", "none") != "none":
		room += 0.05
	var long_hem: bool = sex == "female" and values.get("outer", "original") == "none" \
			and values.get("top", "tee") == "base"
	return clampf(room, -0.14, BASE_ARM_LIMIT if long_hem else 1.0)


## Size of the waist against the plain body. The automatic fits there are lengths.
func _girth(values: Dictionary) -> float:
	return 1.0 + 0.09 * _amount(values, "frame") + 0.25 * _amount(values, "fat") \
			+ 0.05 * _amount(values, "muscle") + 0.16 * _amount(values, "waist") + 0.07 * _amount(values, "hips")


## Moves the joints of both hands with their skin, along the forearm (its y axis).
func _slide_hands(values: Dictionary) -> void:
	var slide := 0.0
	for key: String in HAND_SLIDE_M:
		slide += HAND_SLIDE_M[key] * _amount(values, key)
	if is_equal_approx(slide, _hand_slide):
		return
	var rig := actor._skeleton
	# All parts share one imported skin: this actor needs its own.
	if _skin == null:
		_skin = actor._parts[0].skin.duplicate() as Skin
		for part: MeshInstance3D in actor._parts:
			part.skin = _skin
	for hand: String in ["mixamorig_LeftHand", "mixamorig_RightHand"]:
		var bone := rig.find_bone(hand)
		var rest := rig.get_bone_rest(bone)
		rest.origin.y += slide - _hand_slide
		rig.set_bone_rest(bone, rest)
		rig.set_bone_pose_position(bone, rest.origin)
	for bind: int in _skin.get_bind_count():
		var bone := _skin.get_bind_bone(bind)
		if bone < 0:
			bone = rig.find_bone(_skin.get_bind_name(bind))
		_skin.set_bind_pose(bind, rig.get_bone_global_rest(bone).affine_inverse())
	_hand_slide = slide


func _fit_grip() -> void:
	WeaponGrip.fit(actor, _values.get("gloves", "none") != "none")
	# The gun hangs on the bone, which arm_room leaves in place.
	if actor._firearm_pivot != null:
		var rig := actor._skeleton
		var hand := rig.get_bone_global_pose(rig.find_bone(StyleAActor.RIGHT_HAND_BONE)).basis
		actor._firearm_pivot.position = hand.inverse() * (Vector3.LEFT * PALM_ROOM_M * _room) + actor._firearm_pivot.basis * (Vector3.UP * AimPose.GRIP_BELOW_M)


## Follow the actual animation time. A seek, pause or loop needs no simulation history.
func _sample_sway() -> void:
	var player := actor._animation
	var motions: Dictionary = SWAY.CURVES[sex]
	var key := String(player.current_animation)
	if not motions.has(key) or player.current_animation_length <= 0.0:
		if _moving:
			for i: int in _moving_parts.size():
				_moving_parts[i].set_blend_shape_value(_shape_indices[i], 0.0)
			_moving = false
		return
	var data: Array = motions[key]
	var stride: int = SWAY.CHANNELS.size()
	var count := floori(float(data.size()) / stride)
	var position := fposmod(player.current_animation_position / player.current_animation_length, 1.0) * count
	var index := floori(position)
	var a := index * stride
	var b := ((index + 1) % count) * stride
	for i: int in _moving_parts.size():
		var column := _channels[i]
		var amount := lerpf(data[a + column], data[b + column], position - index)
		_moving_parts[i].set_blend_shape_value(_shape_indices[i], amount * _gains[i])
	_moving = true


## Update absolutely from the rest state, including every deselected slider.
func apply(values: Dictionary, at_rest: bool = true, crouched: bool = false) -> void:
	apply_count += 1
	_values = values
	_at_rest = at_rest
	_crouched = crouched
	var hair_growth := SurvivorGrooming.hair_growth(_wear)
	var beard_growth := SurvivorGrooming.beard_growth(_wear) if sex == "male" else 0.0
	var names := visible_names(sex, values, beard_growth)
	var fold_hem: bool = crouched and not at_rest and values.get("outer", "original") == "none"
	var girth := _girth(values)
	_room = _arm_room(values) if at_rest else 0.0
	var style := str(values.get("hair", "original"))
	var covered: bool = values.get("hat", "none") != "none"
	var packed: bool = values.get("bag", "none") == "pack"
	var jacket: bool = values.get("outer", "original") == "original"
	var hood: bool = not jacket and values.get("top", "tee") == "hoodie"
	var thin := not jacket and not hood
	var factor := FEMALE_SCALE if sex == "female" else 1.0
	actor.scale = Vector3.ONE * factor * (1.0 + HEIGHT_RANGE * _amount(values, "height"))
	_slide_hands(values)
	_moving_parts.clear()
	_shape_indices.clear()
	_channels.clear()
	_gains.clear()
	for part: MeshInstance3D in actor._parts:
		var id := str(part.name)
		part.visible = names.has(id)
		if not part.visible:
			continue
		var mesh := part.mesh as ArrayMesh
		for index: int in mesh.get_blend_shape_count():
			var key := str(mesh.get_blend_shape_name(index))
			var weight := _amount(values, key)
			if key in SWAY.CHANNELS:
				weight = 0.0
				# The scanned jacket and trousers share a seam. Alternate shirts
				# have independent hems and leave the waistband at rest.
				if id != "bottom_original" or jacket:
					_moving_parts.append(part)
					_shape_indices.append(index)
					_channels.append(SWAY.CHANNELS.find(key))
					_gains.append(PACKED_HAIR_GAIN if id == "hair_long" and packed else 1.0)
			elif key == "trim":
				weight = lerpf(1.0, CROP_TRIM_GROWN, hair_growth) if style == "crop" and not covered else 0.0
			elif key == "hair_growth":
				# The cap hides the grown crown; long ends keep growing under it.
				# Crop shows growth through its trim only.
				if id == "hair_long":
					weight = hair_growth
				else:
					weight = hair_growth if id == "hair_original" and style == "original" and not covered else 0.0
			elif key == "beard_growth":
				# A man without a beard grows stubble from nothing (-1 = no length).
				var bare: bool = id == "beard_stubble" and values.get("beard", "none") == "none"
				weight = beard_growth * 2.0 - 1.0 if bare else beard_growth
			elif key == "tuck":
				weight = 1.0 if style != "original" else 0.0
			elif key == "under_hat":
				weight = 1.0 if covered else 0.0
			elif key == "arm_room":
				weight = _room
			elif key == "crouch_fit":
				weight = girth if fold_hem else 0.0
			elif key == "draw_in" or key == "draw_up":
				# The jacket's lining goes in with the waist, but up to the same height on every body.
				weight = maxf(girth, 1.0) if key == "draw_in" else 1.0
				if jacket and values.get("bottom", "original") == "original":
					weight = 0.0
			elif key in ["bare_wrist", "neck_fit"]:
				weight = 1.0 if values.get("outer", "original") == "none" else 0.0
			elif key == "hair_bundle" or key == "pack_press":
				weight = 1.0 if packed else 0.0
			elif key == "hair_bundle_hat":
				weight = 1.0 if packed and covered else 0.0
			elif key == "hood_fold":
				weight = 1.0 if style == "long" else 0.0
			elif key == "hair_flat":
				weight = 1.0 if thin and not packed else 0.0
			elif key in ["pack_tee", "sling_tee", "hip_tee"]:
				weight = 1.0 if thin else 0.0
			elif key in ["pack_hoodie", "sling_hoodie", "scarf_hoodie", "watch_hoodie",
					"hip_hoodie", "chain_hoodie", "band_hoodie"]:
				weight = 1.0 if hood else 0.0
			elif key in ["scarf_jacket", "watch_jacket", "chain_jacket", "band_jacket"]:
				weight = 1.0 if jacket else 0.0
			elif key == "over_mask":
				weight = 1.0 if values.get("mask", "none") == "cloth" else 0.0
			elif key in ["band_glove", "watch_glove"]:
				weight = 1.0 if values.get("gloves", "none") in ["work", "half"] else 0.0
			# These fits are lengths of the plain body. The sling crosses the chest, which grows less.
			if key.begins_with("hip_"):
				weight *= girth
			elif key.begins_with("sling_"):
				weight *= minf(girth, 1.0)
			part.set_blend_shape_value(index, weight)
		_tint(part, id, values)
	_sample_sway()


## Shows this survivor as the zombie `zombie_id` it became (C plan step 5):
## the same parts, sliders, outfit and wear, the zombie clips of the same
## GLB and the turned shader surfaces. False (nothing changed) when the
## model lacks a zombie clip. Call once, before the first set_look.
func turn_into_zombie(zombie_id: String) -> bool:
	for clip: StringName in ModularZombieLook.CLIPS.values():
		if not actor._animation.has_animation(clip):
			push_error("[survivor] %s has no %s" % [sex, clip])
			return false
	var pattern := ModularZombieLook.pattern_for(zombie_id)
	_turned_pattern = ModularZombieLook.PATTERNS.find(pattern) + 1
	actor._zombie_id = zombie_id
	actor._pattern = pattern
	actor._stride_mps = StyleAModels.pilot_stride_mps(StyleAModels.MODULAR_ZOMBIE)
	actor._run_from_mps = StyleAModels.pilot_run_from_mps("zombie")
	for role: StringName in [StyleAActor.IDLE, StyleAActor.WALK, StyleAActor.RUN, StyleAActor.CRAWL]:
		actor._animation.get_animation(ModularZombieLook.clip_for(role)).loop_mode = Animation.LOOP_LINEAR
	# No idle arm room or crouched hem: those follow the living clips only.
	_at_rest = false
	_crouched = false
	return true


## The runner tint of a turned survivor (shown from the next set_look).
func set_turned_runner(on: bool) -> void:
	_turned_runner = on


func is_turned() -> bool:
	return _turned_pattern > 0


func _tint(part: MeshInstance3D, id: String, values: Dictionary) -> void:
	var surface := 1 if WEAR_SKIN.has(id) else (2 if WEAR_CLOTH.has(id) else 0)
	var marks := SurvivorGrooming.shader_marks(_wear)
	var soil := SurvivorGrooming.soil_amount(_wear)
	var worn: bool = surface != 0 and (soil > 0.0 or marks != SurvivorGrooming.shader_marks({}))
	# A turned survivor shows its pattern on every wear surface, the eyes
	# and the scanned forehead edge, dirty or not.
	var turned: bool = _turned_pattern > 0 and (surface != 0 or id == TURNED_EYES or id == TURNED_SCALP)
	var skin := SKIN_PARTS.has(id) or id.begins_with("body_")
	var hair := id.begins_with("hair_") or id.begins_with("brow_") or id.begins_with("beard_")
	var slot := ""
	if hair:
		slot = id.get_slice("_", 0) + "_color"
	elif id.begins_with("top_") or id in ["outer_original", "hood_inset"]:
		slot = "top_color"
	elif id.begins_with("bottom_") or id == "waist_bridge":
		slot = "bottom_color"
	if not skin and slot.is_empty() and not worn and not turned:
		# Shoes and gloves only ever wear the detail material for wear.
		if _materials.has(id):
			part.material_override = null
		return
	var choice := str(values.get(slot, "original"))
	var changed := TINTS.has(choice)
	# The turned scalp tints its forehead edge like the face.
	var gain := _amount(values, "skin") if skin or id == "outer_original" or (turned and id == TURNED_SCALP) else 0.0
	var fitted: bool = values.get("outer", "original") == "none"
	var cuff: bool = fitted and id in ["hands","body_forearm","wrist_bridge"]
	var textile: bool = id.begins_with("top_") or id in ["bottom_shorts", "bottom_base"]
	var neck: bool = fitted and id in ["face", "neck_liner"]
	var age := _amount(values, "age") if id == "face" else 0.0
	var spots := _amount(values, "freckles") if id == "face" else 0.0
	var locks := id == "hair_long" or id == "hair_nape"
	var join_crown: bool = sex == "female" and id == "hair_original" and values.get("hair", "original") != "original"
	var yoke := id == "hood_inset"
	if not changed and gain == 0.0 and age == 0.0 and spots == 0.0 and not (cuff or neck or textile or locks or yoke or join_crown or worn or turned):
		part.material_override = null
		return
	if not _materials.has(id):
		var material := ShaderMaterial.new()
		material.shader = DETAIL
		var source := part.mesh.surface_get_material(0) as StandardMaterial3D
		var albedo: Texture2D = source.albedo_texture if source != null else null
		var normal: Texture2D = source.normal_texture if source != null else null
		material.set_shader_parameter("cloth", albedo)
		material.set_shader_parameter("surface_normal", normal)
		material.set_shader_parameter("use_map", albedo != null)
		material.set_shader_parameter("use_normal", normal != null)
		material.set_shader_parameter("locks", locks)
		material.set_shader_parameter("nape", id == "hair_nape")
		material.set_shader_parameter("yoke", yoke)
		material.set_shader_parameter("anchor", Vector2(.0065, 1.656) if sex == "female" else Vector2(-.004, 1.64))
		material.set_shader_parameter("face", id == "face")
		material.set_shader_parameter("hair", hair)
		material.set_shader_parameter("jacket", id == "outer_original")
		material.set_shader_parameter("textile", textile)
		material.set_shader_parameter("pullover", id in ["top_tee", "top_base", "top_hoodie"])
		material.set_shader_parameter("woman", sex == "female")
		material.set_shader_parameter("liner", id == "neck_liner")
		_materials[id] = material
	var mat := _materials[id]
	mat.set_shader_parameter("join_crown", join_crown)
	mat.set_shader_parameter("neutral_cuff", cuff)
	mat.set_shader_parameter("neck", neck)
	mat.set_shader_parameter("skin_gain", 1.0 + gain * (0.57 if gain < 0.0 else 0.33))
	mat.set_shader_parameter("age", age)
	mat.set_shader_parameter("freckles", spots)
	mat.set_shader_parameter("intensity", 1.0 if changed else 0.0)
	mat.set_shader_parameter("tint", TINTS.get(choice, Color.WHITE))
	# A cached material forgets the wear of an earlier call.
	mat.set_shader_parameter("wear_surface", surface if worn or turned else 0)
	mat.set_shader_parameter("turned_pattern", _turned_pattern if turned else 0)
	mat.set_shader_parameter("turned_eyes", turned and id == TURNED_EYES)
	mat.set_shader_parameter("turned_scalp", turned and id == TURNED_SCALP)
	mat.set_shader_parameter("turned_runner", turned and _turned_runner)
	mat.set_shader_parameter("soil", soil if worn else 0.0)
	mat.set_shader_parameter("marks_upper", Vector4(marks[0], marks[1], marks[2], marks[3]) if worn else Vector4.ZERO)
	mat.set_shader_parameter("marks_limbs", Vector4(marks[4], marks[5], marks[6], marks[7]) if worn else Vector4.ZERO)
	mat.set_shader_parameter("marks_feet", Vector2(marks[8], marks[9]) if worn else Vector2.ZERO)
	part.material_override = mat


# ------------------------------------------------------------ game actor (C plan 3D)

## For a player in the world: the actor plays its own clips (sync_pose), so
## the idle-only arm room and the crouched hem follow the clip that starts.
## Only a clip change re-applies; nothing runs per frame.
func follow_clips() -> void:
	actor._stride_mps = StyleAModels.pilot_stride_mps(StyleAModels.MODULAR_PERSON)
	actor._run_from_mps = StyleAModels.pilot_run_from_mps("person")
	actor._animation.current_animation_changed.connect(_on_clip_changed)
	actor.pose_changed.connect(func() -> void: _on_clip_changed(actor._animation.current_animation))


## Shows another look with the flags of the clip that plays now. `wear` is
## the visible SurvivorGrooming document ({} = trimmed and clean).
func set_look(values: Dictionary, wear: Dictionary = {}) -> void:
	_wear = wear.duplicate(true) if SurvivorGrooming.is_valid(wear) else {}
	apply(values, _at_rest, _crouched)


func _on_clip_changed(clip: StringName) -> void:
	# A clip that ends says so with "", after the next clip has already started.
	if clip == &"":
		return
	var at_rest: bool = clip == StyleAActor.IDLE and not actor.has_pose()
	var crouched: bool = clip == CROUCH_CLIP
	if at_rest != _at_rest or crouched != _crouched:
		apply(_values, at_rest, crouched)


## Build mode see-through (alpha below 1) and the darkened dead body, as
## StyleAActor.apply_appearance() does for the 13-slot model.
func set_shade(alpha: float, dead: bool) -> void:
	actor.settle_shade(dead)
	for part: MeshInstance3D in actor._parts:
		part.transparency = clampf(1.0 - alpha, 0.0, 1.0)


## The standing height of the shown look (name tags sit above it).
func height_m() -> float:
	return MODEL_HEIGHT_M * actor.scale.y
